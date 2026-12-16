extends RefCounted
## The ring recipe (scripts/endless/eruptions/recipes.gd has the interface): one
## circle of standing stones, 62 to 78 m across, uprights all the way round
## carrying a near-continuous run of lintels. The approach line (-z to +z)
## passes under two door trilithons, near and far: a taller pair of uprights
## with a stretched lintel, 17-19 m clear across under it. Between the doors
## each side holds an even run of narrower bays (squeezed lintels). Seeded:
## size and scale, the door width, and two to four breaks, at least one a side
## and never at a door: a missing lintel, a broken one (stub on one upright,
## rubble below), a snapped upright, or a fallen one lying outward. Sometimes
## an inner arc of low stones or a tall column off the line.
##
## Angles go round from -z (the side nearest the plane): an angle t sits at
## (R sin t, 0, -R cos t), so t = 0 is the near door and PI the far one.

const TempleKit = preload("res://scripts/temple_kit.gd")

## The kit's numbers at scale 1: a column's top (a lintel's seat), half a
## lintel (centre to centre 18.5) and half a capital (the widest part).
const COL_TOP := 30.5
const LINTEL_HALF := 9.25
const CAP := 2.6
## Room kept between the flown width and any stone, m, each side.
const MARGIN := 2.0
## Radius of the column centres, m.
const RADIUS := Vector2(31.0,39.0)
## The uprights' scale, and the door uprights' over it.
const SCALE := Vector2(0.8,0.9)
const DOOR_TALL := Vector2(1.0,1.0)
## A door lintel's depth (up) and width (across) over a side lintel's: a heavier
## beam over the long span, its underside on the capitals like the rest.
const DOOR_DEEP := 1.35
const DOOR_WIDE := 1.2
## A door's clear width between its capitals, m (the flown width is MARGIN less each side).
const GAP := Vector2(21.0,23.0)
## A side bay's lintel squeezed along its length to this share of a whole one.
const SQUEEZE := Vector2(0.6,0.82)
## The rise wave's orders from the near door round to the far one.
const WAVE := 3.0
## The flown line's lowest point over the base, m.
const FLOOR := 2.0

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randf_range(RADIUS.x,RADIUS.y)
	var s := rng.randf_range(SCALE.x,SCALE.y)
	var sd := s*rng.randf_range(DOOR_TALL.x,DOOR_TALL.y)
	var gap := rng.randf_range(GAP.x,GAP.y)
	var xd := gap*0.5+CAP*sd
	var a := asin(xd/r)
	# Each side: n bays from the near door upright (t = a) to the far one (t = PI - a).
	var span := PI-2.0*a
	var want := rng.randf_range(SQUEEZE.x+0.06,SQUEEZE.y-0.06)
	var n := maxi(3,roundi(span/(2.0*asin(LINTEL_HALF*s*want/r))))
	while n > 3 and 2.0*r*sin(span/(2.0*n)) < 2.0*LINTEL_HALF*s*SQUEEZE.x: n -= 1
	while 2.0*r*sin(span/(2.0*n)) > 2.0*LINTEL_HALF*s*SQUEEZE.y: n += 1
	var top_d := COL_TOP*sd
	var line := {"u":Vector3(0.0,0.0,1.0),"half":gap*0.5,"top":top_d}
	var lines := [line]
	# Uprights {t, door, side, k}; bays {a, b (upright indices), state, door}.
	var ups: Array = []
	var bays: Array = []
	var idx := {}  # [side, k] -> upright index
	for side: int in [1,-1]:
		for k in n+1:
			var t := float(side)*(a+span*k/n)
			idx[Vector2i(side,k)] = ups.size()
			ups.append({"t":t,"door":k == 0 or k == n,"side":side,"k":k,"bays":[]})
	var add_bay := func(i: int, j: int, door: bool) -> void:
		bays.append({"a":i,"b":j,"state":&"whole","door":door,"flip":false})
		(ups[i].bays as Array).append(bays.size()-1)
		(ups[j].bays as Array).append(bays.size()-1)
	add_bay.call(idx[Vector2i(-1,0)],idx[Vector2i(1,0)],true)
	add_bay.call(idx[Vector2i(1,n)],idx[Vector2i(-1,n)],true)
	for side: int in [1,-1]:
		for k in n: add_bay.call(idx[Vector2i(side,k)],idx[Vector2i(side,k+1)],false)
	# Breaks: one or two a side, two bays apart at least, never at a door.
	var fallen := {}
	var snapped := {}
	var third := 1 if rng.randf() < 0.5 else -1
	for side: int in [1,-1]:
		var count := 2 if side == third and rng.randf() < 0.4 else 1
		var used: Array = []
		for c in count:
			for tries in 8:
				# A slot: an inner upright k (1..n-1) or the bay k (0..n-1) after it.
				var k := rng.randi_range(1,n-1)
				var on_up := rng.randf() < 0.45
				var near_used := false
				for u: int in used: near_used = near_used or absi(u-k) < 3
				if near_used: continue
				used.append(k)
				var ui: int = idx[Vector2i(side,k)]
				if on_up:
					if rng.randf() < 0.5: fallen[ui] = &"lying" if rng.randf() < 0.5 else &"drums"
					else: snapped[ui] = true
					# Its lintels: one gone, the other broken (stub on the far upright) or gone.
					var bs: Array = ups[ui].bays
					var keep := rng.randi_range(0,1)
					for q in bs.size():
						var bay: Dictionary = bays[bs[q]]
						if q == keep and rng.randf() < 0.6:
							bay.state = &"broken"
							bay.flip = bay.a == ui  # the stub sits on the other upright
						else: bay.state = &"gone"
				else:
					var bay: Dictionary = bays[(ups[ui].bays as Array)[1] if side == 1 else (ups[ui].bays as Array)[0]]
					bay.state = &"broken" if rng.randf() < 0.45 else &"gone"
					bay.flip = rng.randf() < 0.5
				break
	var pieces: Array = []
	# A broken lintel's ground rubble must stay off the line; else it is just gone.
	for bay: Dictionary in bays:
		if bay.state == &"broken" and _blocks(&"lintel_broken",_lintel_xf(ups,bay,r,s,sd,xd),lines): bay.state = &"gone"
	var carries := {}
	for bay: Dictionary in bays:
		match bay.state:
			&"whole":
				carries[bay.a] = true
				carries[bay.b] = true
			&"broken":
				carries[bay.b if bay.flip else bay.a] = true
	for i in ups.size():
		var u: Dictionary = ups[i]
		var t := float(u.t)
		var o := _order(t)
		u.piece = pieces.size()
		if fallen.has(i):
			pieces.append_array(_fallen(rng,fallen[i],t,r,s,o,lines))
			continue
		if u.door:
			# Door uprights square to the line, so their capitals face it flat.
			var b := Basis.from_scale(Vector3.ONE*sd)
			pieces.append({"id":&"column","xf":Transform3D(b,_at(u,r,xd)),"order":o})
			continue
		var b := Basis(Vector3.UP,-t).scaled(Vector3.ONE*s)
		if snapped.has(i):
			pieces.append({"id":&"column_broken","xf":Transform3D(b,_at(u,r,xd)),"order":o,"ground":true})
		elif carries.has(i):
			pieces.append({"id":&"column","xf":Transform3D(b,_at(u,r,xd)),"order":o})
		else:
			pieces.append({"id":&"column","xf":Transform3D(b,_at(u,r,xd)),"order":o,"ground":true})
	var lintels := 0
	for bay: Dictionary in bays:
		if bay.state == &"whole":
			var o := maxf(_order(ups[bay.a].t),_order(ups[bay.b].t))+0.8
			pieces.append({"id":&"lintel","xf":_lintel_xf(ups,bay,r,s,sd,xd),"order":o})
			lintels += 1
	# A broken lintel's rubble lies inside and outside its bay: only where it
	# meets no other stone than its own two uprights.
	for bay: Dictionary in bays:
		if bay.state != &"broken": continue
		var xf := _lintel_xf(ups,bay,r,s,sd,xd)
		if _hits(&"lintel_broken",xf,pieces,[ups[bay.a].piece,ups[bay.b].piece]): continue
		var o := maxf(_order(ups[bay.a].t),_order(ups[bay.b].t))+0.8
		pieces.append({"id":&"lintel_broken","xf":xf,"order":o})
	# Sometimes something inside, off the line, on one side.
	var variant := 0
	var roll := rng.randf()
	if roll < 0.3: variant = 1
	elif roll < 0.55: variant = 2
	var inner: Array = []
	if variant > 0:
		var mid := PI*0.5*(1.0 if rng.randf() < 0.5 else -1.0)
		if variant == 1: inner = _inner_arc(rng,mid,r,s,lines,pieces)
		else: inner = _inner_column(rng,mid,span*0.5,r,s,lines,pieces)
		if inner.is_empty(): variant = 0
	pieces.append_array(inner)
	# The openings: the near and far doors, the flown width measured off the pieces.
	var w := 2.0*(_clear(pieces,line)-MARGIN)-0.2
	var h := top_d-MARGIN-FLOOR-0.1
	var openings: Array = []
	var zc := r*cos(a)
	for k in 2:
		openings.append({"at":Vector3(0.0,FLOOR+h*0.5,-zc if k == 0 else zc),"size":Vector2(w,h),
			"axis":Vector3(0.0,0.0,1.0),"line":0,"end":&"entry" if k == 0 else &"exit"})
	return {"pieces":pieces,"openings":openings,"variant":variant,"diameter":r*2.0,"scale":s,
		"door_scale":sd,"bays":n*2+2,"lintels":lintels,"turn":true,"skew":0.0}

## An upright's foot: door uprights stand exactly xd off the line.
static func _at(u: Dictionary, r: float, xd: float) -> Vector3:
	var t := float(u.t)
	if u.door: return Vector3(xd*signf(sin(t)),0.0,-r*cos(t))
	return Vector3(r*sin(t),0.0,-r*cos(t))

## A rise order by angle: 0 at the near door, WAVE at the far one, both sides at once.
static func _order(t: float) -> float:
	return WAVE*absf(wrapf(t,-PI,PI))/PI

## A bay's lintel from upright a to b, stretched or squeezed along its length to
## meet both. A door bay's lintel takes the door scale; a side bay's the side
## scale, so where it meets a taller door upright its end sits in that shaft.
static func _lintel_xf(ups: Array, bay: Dictionary, r: float, s: float, sd: float, xd: float) -> Transform3D:
	var p0 := _at(ups[bay.a],r,xd)
	var p1 := _at(ups[bay.b],r,xd)
	var sc := sd if bay.door else s
	var deep := DOOR_DEEP if bay.door else 1.0
	var wide := DOOR_WIDE if bay.door else 1.0
	var d := p1-p0
	var yaw := atan2(-d.z,d.x)
	# A broken lintel's stub is on its local -x end (upright a); flipped, on b.
	var turn := PI if bay.flip and bay.state == &"broken" else 0.0
	var kx := d.length()/(2.0*LINTEL_HALF*sc)
	var o := (p0+p1)*0.5+Vector3(0.0,COL_TOP*sc*(1.0-deep),0.0)
	return Transform3D(Basis(Vector3.UP,yaw+turn)*Basis.from_scale(Vector3(kx*sc,sc*deep,sc*wide)),o)

## A fallen upright at angle t: lying outward whole, or a snapped stump with its drums strewn outward.
static func _fallen(rng: RandomNumberGenerator, kind: StringName, t: float, r: float, s: float, o: float, lines: Array) -> Array:
	var out_dir := Vector3(sin(t),0.0,-cos(t))
	var tangent := Vector3(cos(t),0.0,sin(t))
	if kind == &"lying":
		for twist: float in [rng.randf_range(-0.25,0.25),0.0]:
			# Shaft (local y) outward, local z up, a little turned.
			var b := Basis(Vector3.UP,twist)*Basis(tangent,out_dir,Vector3.UP)
			var xf := Transform3D(b.scaled(Vector3.ONE*s),out_dir*(r+0.5)+Vector3(0.0,2.5*s,0.0))
			if not _blocks(&"column",xf,lines): return [{"id":&"column","xf":xf,"order":o+0.3,"ground":true}]
		return []
	var stump := Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s),out_dir*r)
	var drums := Transform3D(Basis(Vector3.UP,PI*0.5-t+rng.randf_range(-0.2,0.2)).scaled(Vector3.ONE*s),out_dir*r)
	var out: Array = [{"id":&"column_broken","xf":stump,"order":o,"ground":true}]
	if not _blocks(&"column_drums",drums,lines): out.append({"id":&"column_drums","xf":drums,"order":o+0.3,"ground":true})
	return out

## A short arc of low stones inside the ring round angle `mid`, kept off the line and the uprights.
static func _inner_arc(rng: RandomNumberGenerator, mid: float, r: float, s: float, lines: Array, placed: Array) -> Array:
	var ss := s*rng.randf_range(0.75,0.9)
	var ri := r-rng.randf_range(6.0,9.0)*s
	var id := &"street_stump" if rng.randf() < 0.6 else &"column_broken"
	var n := rng.randi_range(3,5)
	var step := (5.0*ss+2.0)/ri
	var out: Array = []
	for k in n:
		var t := mid+(k-(n-1)*0.5)*step
		var at := Vector3(ri*sin(t),0.0,-ri*cos(t))
		var xf := Transform3D(Basis(Vector3.UP,-t+rng.randf_range(-0.3,0.3)).scaled(Vector3.ONE*ss),at)
		if _blocks(id,xf,lines) or _hits(id,xf,placed+out): continue
		out.append({"id":id,"xf":xf,"order":_order(t)+0.5+out.size()*0.2,"ground":true})
	return out if out.size() >= 2 else []

## One tall column inside the ring near angle `mid` (a side), off the line and the ring.
static func _inner_column(rng: RandomNumberGenerator, mid: float, half_q: float, r: float, s: float, lines: Array, placed: Array) -> Array:
	var cs := s*rng.randf_range(1.05,1.2)
	for tries in 6:
		var t := mid+rng.randf_range(-0.3,0.3)*half_q
		var rho := rng.randf_range(r*0.55,r-6.0*s)
		var at := Vector3(rho*sin(t),0.0,-rho*cos(t))
		var xf := Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*cs),at)
		if _blocks(&"column",xf,lines) or _hits(&"column",xf,placed): continue
		return [{"id":&"column","xf":xf,"order":_order(t)+0.5,"ground":true}]
	return []

## Whether a piece's boxes (as boxes in the ruin's frame, 1 m apart allowed
## to touch) meet any of `placed` other than those at the indices in `skip`.
static func _hits(id: StringName, xf: Transform3D, placed: Array, skip: Array = []) -> bool:
	for b: AABB in TempleKit.boxes(id):
		var w: AABB = xf*b
		for i in placed.size():
			if i in skip: continue
			var p: Dictionary = placed[i]
			for b2: AABB in TempleKit.boxes(p.id):
				var o: AABB = (p.xf as Transform3D)*b2
				var lo := Vector3(maxf(w.position.x,o.position.x),maxf(w.position.y,o.position.y),maxf(w.position.z,o.position.z))
				var hi := Vector3(minf(w.end.x,o.end.x),minf(w.end.y,o.end.y),minf(w.end.z,o.end.z))
				if hi.x-lo.x > 0.5 and hi.y-lo.y > 0.0 and hi.z-lo.z > 0.5: return true
	return false

## Whether a piece's boxes (their turned AABBs, as the shared code collides them)
## reach into the line's flown slab (half wide, ground to top).
static func _blocks(id: StringName, xf: Transform3D, lines: Array) -> bool:
	for line: Dictionary in lines:
		for b: AABB in TempleKit.boxes(id):
			var w: AABB = xf*b
			if w.end.y > 0.0 and w.position.y < float(line.top)-0.05 and w.position.x < float(line.half) and w.end.x > -float(line.half): return true
	return false

## The nearest any piece's collision box comes to the line (x = 0), among boxes below its top.
static func _clear(pieces: Array, line: Dictionary) -> float:
	var out := INF
	for p: Dictionary in pieces:
		for b: AABB in TempleKit.boxes(p.id):
			var w: AABB = (p.xf as Transform3D)*b
			if w.end.y <= 0.0 or w.position.y >= float(line.top)-0.05: continue
			if w.position.x > 0.0: out = minf(out,w.position.x)
			elif w.end.x < 0.0: out = minf(out,-w.end.x)
			else: out = 0.0
	return out
